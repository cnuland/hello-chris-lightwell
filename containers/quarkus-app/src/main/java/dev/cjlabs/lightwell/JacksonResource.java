package dev.cjlabs.lightwell;

import com.fasterxml.jackson.dataformat.javaprop.JavaPropsMapper;
import com.fasterxml.jackson.dataformat.xml.XmlMapper;
import jakarta.ws.rs.GET;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.core.MediaType;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * Proves the Jackson dataformat libraries resolved through the lab
 * Artifactory actually work at runtime, and reports which Jackson build is
 * loaded. The same GAV (2.21.2) exists upstream on Maven Central AND as a
 * Red Hat Lightwell "validated" rebuild — the pipeline demo swaps one for
 * the other via virtual-repo resolution order (doc/issues.md Issue #1).
 */
@Path("/jackson")
public class JacksonResource {

    @GET
    @Produces(MediaType.TEXT_PLAIN)
    public String demo() throws Exception {
        Map<String, Object> payload = new LinkedHashMap<>();
        payload.put("lab", "hello-chris-lightwell");
        payload.put("tier", "validated");
        payload.put("artifact", "jackson-dataformat-properties");

        JavaPropsMapper props = new JavaPropsMapper();
        XmlMapper xml = new XmlMapper();

        return "jackson-core version:       " + com.fasterxml.jackson.core.json.PackageVersion.VERSION + "\n"
             + "dataformat-properties ver:  " + props.version() + "\n"
             + "dataformat-xml version:     " + xml.version() + "\n"
             + "--- java-properties output ---\n"
             + props.writeValueAsString(payload)
             + "--- xml output ---\n"
             + xml.writerWithDefaultPrettyPrinter().writeValueAsString(payload) + "\n";
    }
}
